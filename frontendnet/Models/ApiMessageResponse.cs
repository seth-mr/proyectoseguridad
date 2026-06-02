namespace frontendnet.Models;

public class ApiMessageResponse
{
    public string? Message { get; set; }

    public string? Mensaje
    {
        get => Message;
        set
        {
            if (string.IsNullOrWhiteSpace(Message))
                Message = value;
        }
    }
}