namespace frontendnet.Models;

public class CarritoLineaViewModel
{
    public required Producto Producto { get; set; }

    public int Cantidad { get; set; }

    public int MaxCantidad { get; set; }

    public decimal Subtotal => Producto.Precio * Cantidad;
}